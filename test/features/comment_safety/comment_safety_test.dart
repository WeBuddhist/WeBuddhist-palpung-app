import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/di/core_providers.dart';
import 'package:flutter_pecha/core/l10n/generated/app_localizations.dart';
import 'package:flutter_pecha/core/storage/preferences_service.dart';
import 'package:flutter_pecha/features/auth/domain/entities/user.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/auth_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/state_providers.dart';
import 'package:flutter_pecha/features/auth/presentation/providers/user_notifier.dart';
import 'package:flutter_pecha/features/auth/presentation/state/auth_state.dart';
import 'package:flutter_pecha/features/auth/presentation/state/user_state.dart';
import 'package:flutter_pecha/features/comment_safety/blocked_people.dart';
import 'package:flutter_pecha/features/comment_safety/blocked_people_screen.dart';
import 'package:flutter_pecha/features/comment_safety/comment_safety_actions.dart';
import 'package:flutter_pecha/features/connect/domain/entities/connect_post_comment.dart';
import 'package:flutter_pecha/features/connect/presentation/widgets/connect_post_comment_tile.dart';
import 'package:flutter_pecha/features/feedback/domain/entities/feedback_receipt.dart';
import 'package:flutter_pecha/features/feedback/domain/entities/help_topic.dart';
import 'package:flutter_pecha/features/feedback/presentation/providers/feedback_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends StateNotifier<AuthState> implements AuthNotifier {
  _Auth() : super(const AuthState(isLoggedIn: true));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Me extends StateNotifier<UserState> implements UserNotifier {
  _Me()
    : super(
        const UserState(
          user: User(id: 'me', firstName: 'Me', email: 'me@example.com'),
        ),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Answers every request with [status], keeping what was sent.
class _Server extends Interceptor {
  int status = 201;
  final sent = <RequestOptions>[];

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    sent.add(options);
    final response = Response<void>(
      requestOptions: options,
      statusCode: status,
    );
    status < 300
        ? handler.resolve(response)
        : handler.reject(
          DioException.badResponse(
            statusCode: status,
            requestOptions: options,
            response: response,
          ),
        );
  }
}

class _Feedback extends Fake implements SendFeedback {
  _Feedback(this.messages);

  final List<(String, HelpTopic?)> messages;

  @override
  Future<FeedbackReceipt> call({
    required String message,
    List<String> imagePaths = const [],
    HelpTopic? topic,
  }) async {
    messages.add((message, topic));
    return const FeedbackReceipt();
  }
}

ConnectPostComment _comment(String id, String email, {String? parent}) =>
    ConnectPostComment(
      id: id,
      postId: 'post',
      parentCommentId: parent,
      user: ConnectPostCommentUser(firstName: 'Pema', email: email),
      text: 'text of $id',
    );

/// Post comments as the post page shows them.
class _Comments extends ConsumerWidget {
  const _Comments(this.comments);

  final List<ConnectPostComment> comments;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView(
    children: [
      for (final comment in withoutBlocked(
        comments,
        blocked: ref.watch(hiddenAuthorsProvider),
        idOf: (c) => c.id,
        parentIdOf: (c) => c.parentCommentId,
        authorOf: (c) => authorKey(email: c.user.email),
      ))
        ConnectPostCommentTile(comment: comment, postId: 'post'),
    ],
  );
}

void main() {
  late _Server server;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPreferencesService.instance.clear();
    server = _Server();
  });

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    bool enabled = true,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          commentSafetyEnabledProvider.overrideWithValue(enabled),
          authProvider.overrideWith((ref) => _Auth()),
          userProvider.overrideWith((ref) => _Me()),
          dioProvider.overrideWithValue(Dio()..interceptors.add(server)),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final menu = find.byType(CommentSafetyMenu);

  testWidgets("blocking hides someone's comments and the replies under them", (
    tester,
  ) async {
    await pump(
      tester,
      _Comments([
        _comment('a', 'pema@example.com'),
        _comment('b', 'other@example.com', parent: 'a'),
        _comment('c', 'other@example.com'),
        _comment('mine', 'me@example.com'),
      ]),
    );
    // Not on my own comment.
    expect(menu, findsNWidgets(3));

    await tester.tap(menu.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Block this person'));
    await tester.pumpAndSettle();
    expect(find.text('Block Pema?'), findsOneWidget);
    await tester.tap(find.text('Block'));
    await tester.pumpAndSettle();

    expect(find.text('Pema is blocked'), findsOneWidget);
    expect(find.text('text of a'), findsNothing);
    expect(find.text('text of b'), findsNothing);
    expect(find.text('text of c'), findsOneWidget);
    expect(find.text('text of mine'), findsOneWidget);
  });

  testWidgets('Cancel blocks nobody', (tester) async {
    await pump(tester, _Comments([_comment('a', 'pema@example.com')]));
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Block this person'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('text of a'), findsOneWidget);
  });

  testWidgets('Blocked people lists them, and Unblock takes them off', (
    tester,
  ) async {
    await SharedPreferencesService.instance.set<String>(
      'blocked_people_me',
      '{"email:pema@example.com":"Pema"}',
    );
    await pump(tester, const BlockedPeopleScreen());
    expect(find.text('Pema'), findsOneWidget);
    await tester.tap(find.text('Unblock'));
    await tester.pumpAndSettle();
    expect(find.text('Pema'), findsNothing);
    expect(find.text("You haven't blocked anyone."), findsOneWidget);
    expect(
      await SharedPreferencesService.instance.get<String>('blocked_people_me'),
      '{}',
    );
  });

  Future<void> report(WidgetTester tester) async {
    await tester.tap(menu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Spam or scams'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit report'));
    await tester.pumpAndSettle();
  }

  testWidgets('a report reaches the moderators', (tester) async {
    await pump(tester, _Comments([_comment('a', 'pema@example.com')]));
    await report(tester);
    expect(server.sent.single.path, endsWith('/comments/a/reports'));
    expect(server.sent.single.data, {'reason': 'SPAM'});
    expect(find.text('Thank you for the feedback'), findsOneWidget);
  });

  testWidgets('a second report counts as sent; a failed one says so', (
    tester,
  ) async {
    await pump(tester, _Comments([_comment('a', 'pema@example.com')]));
    server.status = 409;
    await report(tester);
    expect(find.text('Thank you for the feedback'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    server.status = 500;
    await report(tester);
    expect(find.text("Couldn't send report"), findsOneWidget);
  });

  test('a verse comment, which has no route, goes to the team', () async {
    final messages = <(String, HelpTopic?)>[];
    final container = ProviderContainer(
      overrides: [
        sendFeedbackProvider.overrideWith((ref) => _Feedback(messages)),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sendReportProvider)(
      ReportTarget.verseComment,
      'v1',
      reason: 'SPAM',
      note: 'again',
    );
    expect(messages.single.$1, contains('v1: SPAM (again)'));
    expect(messages.single.$2, HelpTopic.reportProblem);
  });

  testWidgets('switched off, there is no menu and nobody is hidden', (
    tester,
  ) async {
    await SharedPreferencesService.instance.set<String>(
      'blocked_people_me',
      '{"email:pema@example.com":"Pema"}',
    );
    await pump(
      tester,
      _Comments([_comment('a', 'pema@example.com')]),
      enabled: false,
    );
    expect(menu, findsNothing);
    expect(find.text('text of a'), findsOneWidget);
  });
}
