// Crawler for the reader, as a guest: opens one text and taps every button
// around it: the bar at the top, the verses, the sections pill, and what the
// bar's buttons open (font size, languages, more, search). See
// support/crawler.dart for what counts as a failure.
//
// The plan tasks in crawler_guest_test.dart open the reader inside a plan;
// this is the reader on its own, where a text counts as opened once one of
// its verses is on screen (#1429).

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_pecha/core/config/router/app_router.dart';
import 'package:flutter_pecha/core/config/router/app_routes.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_actions/reader_verse_sheet.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_content/interlinear_segment_item.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_content/reader_sections_pill.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_content/segment_item.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/crawler.dart';
import 'support/harness.dart';
import 'support/session.dart';

/// Praises to the Twenty-One Taras: a Tibetan text with sections,
/// translations in seven languages and commentaries on its verses.
const _textId = 'HyUbHGlzS9LsSrgiFQNYE';

void main() {
  initBinding();

  testWidgets('crawl the reader as a guest', (tester) async {
    addTearDown(printCrawlReport);
    final container = await launchApp(tester);
    final router = container.read(appRouterProvider);
    await enterAsGuest(tester, name: 'Reader crawler');
    await wait(tester, 2);

    const path = '/reader/$_textId';
    final verse = find.byWidgetPredicate(
      (w) => w is SegmentItem || w is InterlinearSegmentItem,
    );
    final verseSheet = find.byType(ReaderVerseSheet);

    String topLocation() =>
        router.routerDelegate.currentConfiguration.last.matchedLocation;

    // The text on screen with no verse open; a tap that left it, or opened a
    // verse, is undone.
    Future<void> openText() async {
      if (topLocation() != path) {
        router.go(AppRoutes.home);
        await wait(tester, 1);
        unawaited(router.push(path));
        await wait(tester, 2);
      }
      await waitFor(tester, verse, timeout: 40, reason: 'verses of the text');
      if (verseSheet.evaluate().isNotEmpty) {
        await tapIt(
          tester,
          find.descendant(of: verseSheet, matching: find.byTooltip('Close')),
        );
      }
    }

    await openText();
    await wait(tester, 2);
    await shot('crawl-reader');
    await crawlScreen(tester, 'Reader', restore: openText, maxTaps: 25);

    // What the bar's buttons open. The crawl above opened and closed each;
    // here every control inside is tapped too.
    final buttons = {
      'Font size': find.byTooltip('Font size'),
      'Languages': find.byTooltip('Languages'),
      'Search': find.byTooltip('Search'),
      'More': find.widgetWithIcon(IconButton, Icons.more_vert),
    };
    for (final MapEntry(key: button, value: opener) in buttons.entries) {
      await openText();
      expect(opener, findsOneWidget, reason: 'the reader\'s "$button" button');
      Future<void> open() async {
        await openText();
        // Still open: a tap inside only changed something.
        if (opener.hitTestable().evaluate().isEmpty) return;
        await tapIt(tester, opener, settle: 2);
      }

      await open();
      await shot('crawl-reader-$button');
      await crawlScreen(tester, 'Reader: $button', restore: open, maxTaps: 20);
      router.go(AppRoutes.home);
      await wait(tester, 1);
    }

    // The sections list, from the pill that names the section on screen.
    await openText();
    final pill = find.byType(ReaderSectionsPill);
    Future<void> openSections() async {
      await openText();
      if (find.text('Sections').hitTestable().evaluate().isNotEmpty) return;
      await tapIt(tester, pill, settle: 2);
    }

    await openSections();
    await shot('crawl-reader-sections');
    await crawlScreen(
      tester,
      'Reader: Sections',
      restore: openSections,
      maxTaps: 12,
    );

    expect(crawlErrors(), isEmpty, reason: 'taps that threw or overflowed');
  }, timeout: const Timeout(Duration(minutes: 20)));
}
