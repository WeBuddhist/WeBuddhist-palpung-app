import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/config/api_config.dart';
import 'package:flutter_pecha/core/constants/app_assets.dart';
import 'package:flutter_pecha/core/di/core_providers.dart';
import 'package:flutter_pecha/core/extensions/context_ext.dart';
import 'package:flutter_pecha/core/network/interceptors/retry_interceptor.dart';
import 'package:flutter_pecha/core/utils/app_logger.dart';
import 'package:flutter_pecha/core/widgets/destructive_confirmation_dialog.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/widgets/login_drawer.dart';
import 'package:flutter_pecha/features/comment_safety/blocked_people.dart';
import 'package:flutter_pecha/features/connect/presentation/widgets/connect_action_menu.dart';
import 'package:flutter_pecha/features/feedback/domain/entities/help_topic.dart';
import 'package:flutter_pecha/features/feedback/presentation/providers/feedback_providers.dart';
import 'package:flutter_pecha/features/group_chat/presentation/utils/chat_report_reason.dart';
import 'package:flutter_pecha/features/group_chat/presentation/widgets/group_chat_report_sheet.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final _logger = AppLogger('CommentSafety');

enum ReportTarget { post, postComment, verseComment }

typedef SendReport =
    Future<void> Function(
      ReportTarget target,
      String id, {
      required String reason,
      String? note,
    });

/// Sends one report. Throws when it did not arrive.
final sendReportProvider = Provider<SendReport>((ref) {
  return (target, id, {required reason, note}) async {
    // The backend takes reports of posts and their comments. For the verse
    // of the day it has no such route, so those go to the WeBuddhist team.
    if (target == ReportTarget.verseComment) {
      await ref.read(sendFeedbackProvider)(
        message:
            'Report of verse of the day comment $id: $reason'
            '${note == null ? '' : ' ($note)'}',
        topic: HelpTopic.reportProblem,
      );
      return;
    }
    final path =
        target == ReportTarget.post
            ? ApiConfig.postsV2Path
            : ApiConfig.commentsV2Path;
    try {
      await ref
          .read(dioProvider)
          .post<void>(
            '$path/$id/reports',
            data: {'reason': reason, if (note != null) 'description': note},
            options: Options(extra: {RetryInterceptor.noRetryKey: true}),
          );
    } on DioException catch (e) {
      // Reported by this member before: it is with the moderators already.
      if (e.response?.statusCode != 409) rethrow;
    }
  };
});

/// Asks why, sends the report and says how it went.
Future<void> reportContent(
  BuildContext context,
  WidgetRef ref, {
  required ReportTarget target,
  required String id,
}) async {
  final auth = ref.read(authProvider);
  if (auth.isGuest || !auth.isLoggedIn) {
    LoginDrawer.show(context, ref, feature: 'report');
    return;
  }
  // Read now: the comment may be gone from the screen by the time it is sent.
  final send = ref.read(sendReportProvider);
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final submission = await showChatReportSheet(context);
  if (submission == null) return;
  String said;
  try {
    await send(
      target,
      id,
      reason: chatReportReasonWireValue(submission.reason),
      note: chatReportDescription(
        submission.reason,
        note: submission.note,
        offTopicLabel: l10n.group_chat_report_reason_off_topic,
      ),
    );
    said = l10n.group_chat_report_thanks;
  } catch (e) {
    _logger.warning('Could not send a report: $e');
    said = l10n.group_chat_report_failed;
  }
  if (messenger.mounted) {
    messenger.showSnackBar(SnackBar(content: Text(said)));
  }
}

/// Hides this person's comments once the member is sure.
Future<void> confirmBlock(
  BuildContext context,
  WidgetRef ref, {
  required String author,
  required String name,
}) async {
  // Read now: blocking takes the comment that asked off the screen.
  final people = ref.read(blockedPeopleProvider.notifier);
  final said = context.l10n.comment_blocked(name);
  final messenger = ScaffoldMessenger.of(context);
  final sure = await showDestructiveConfirmationDialog(
    context,
    title: context.l10n.comment_block_title(name),
    message: context.l10n.comment_block_message,
    confirmLabel: context.l10n.comment_block_confirm,
  );
  if (sure != true) return;
  await people.block(author, name);
  if (messenger.mounted) {
    messenger.showSnackBar(SnackBar(content: Text(said)));
  }
}

/// Report and Block for someone else's comment.
class CommentSafetyMenu extends ConsumerWidget {
  const CommentSafetyMenu({
    super.key,
    required this.target,
    required this.commentId,
    required this.author,
    required this.name,
    this.iconColor,
  });

  final ReportTarget target;
  final String commentId;

  /// From [authorKey]. Null when the comment does not say who wrote it.
  final String? author;
  final String name;
  final Color? iconColor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final author = this.author;
    return ConnectActionMenu(
      iconColor: iconColor,
      extras: [
        ConnectMenuEntry(
          icon: AppAssets.flag,
          label: context.l10n.group_chat_report,
          onTap:
              () => reportContent(context, ref, target: target, id: commentId),
        ),
        if (author != null)
          ConnectMenuEntry(
            icon: AppAssets.prohibit,
            label: context.l10n.comment_block,
            onTap: () => confirmBlock(context, ref, author: author, name: name),
          ),
      ],
    );
  }
}
