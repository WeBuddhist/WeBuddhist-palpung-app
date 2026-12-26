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
import 'package:flutter_pecha/features/practice/presentation/widgets/bookmark_card.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_actions/reader_verse_sheet.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_content/interlinear_segment_item.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_content/reader_sections_pill.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_content/reader_sections_sheet.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_content/segment_item.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_settings/reader_languages_sheet.dart';
import 'package:flutter_pecha/features/reader/presentation/widgets/reader_settings/reader_sheet.dart';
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

    // With a translation on, each section's title is in both languages, the
    // original first; checked before the taps below change the languages.
    await openText();
    await wait(tester, 2);
    await tapIt(tester, find.byTooltip('Languages'), settle: 2);
    final translation = find.descendant(
      of: find.byType(ReaderLanguagesSheet),
      matching: find.byType(ReaderSheetSwitch),
    );
    await tapIt(tester, translation.last, settle: 3);
    await shot('crawl-reader-translation');
    Navigator.of(tester.element(find.byType(ReaderLanguagesSheet))).pop();
    await wait(tester, 3);
    await shot('crawl-reader-both');
    final sections = find.byType(ReaderSectionsSheet);
    final titles = find.descendant(
      of: sections,
      matching: find.byType(InkWell),
    );
    List<List<String>> titledInBoth() =>
        [
          for (final row in titles.evaluate())
            [
              for (final text
                  in find
                      .descendant(
                        of: find.byElementPredicate((e) => e == row),
                        matching: find.byType(Text),
                      )
                      .evaluate())
                (text.widget as Text).data ?? '',
            ],
        ].where((texts) {
          final original = texts.indexWhere(
            RegExp('[\u0F40-\u0FBC]{2}').hasMatch,
          );
          final translated = texts.indexWhere(RegExp('[A-Za-z]{3}').hasMatch);
          return original >= 0 && translated > original;
        }).toList();
    // The translation can take a slow server many seconds to send, so the
    // sections are opened again until it is there.
    final end = DateTime.now().add(const Duration(seconds: 60));
    var both = <List<String>>[];
    while (true) {
      await tapIt(tester, find.byType(ReaderSectionsPill), settle: 2);
      both = titledInBoth();
      if (both.isNotEmpty || DateTime.now().isAfter(end)) break;
      Navigator.of(tester.element(sections)).pop();
      await wait(tester, 3);
    }
    await shot('crawl-reader-sections-both');
    expect(both, isNotEmpty, reason: 'a section titled in both languages');
    router.go(AppRoutes.home);
    await wait(tester, 1);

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

    // A row of the list, not its close button.
    final sectionRow = find.descendant(
      of: find.byType(ReaderSectionsSheet),
      matching: find.byType(InkWell),
    );
    await openSections();
    await shot('crawl-reader-sections');
    await crawlScreen(
      tester,
      'Reader: Sections',
      restore: openSections,
      maxTaps: 12,
    );

    // The sheet under a verse, tab by tab: what each lists, and the verse's
    // Copy, Bookmark and Share.
    final tabBar = find.byType(ReaderResourceTabBar);
    ReaderResourceTabBar tabsShown() =>
        tester.widget<ReaderResourceTabBar>(tabBar);
    Future<void> openVerse() async {
      if (topLocation() == path && verseSheet.evaluate().isNotEmpty) return;
      // A title or a colophon has nothing about it: past the verses on
      // screen, the second section, the praises themselves, is tried.
      for (var round = 0; round < 2; round++) {
        await openText();
        if (round == 1) {
          await openSections();
          await tapIt(tester, sectionRow.at(1), settle: 2);
          await openText();
        }
        for (var i = 0; i < 4; i++) {
          final shown = verse.hitTestable();
          if (shown.evaluate().length <= i) break;
          await tester.tap(shown.at(i), warnIfMissed: false);
          await waitFor(tester, verseSheet, reason: 'the sheet of a verse');
          await wait(tester, 2.5);
          if (tabsShown().tabs.isNotEmpty) return;
          await openText();
        }
      }
      fail('none of the verses tried has a commentary, version or video');
    }

    await openVerse();
    final tabs = tabsShown().tabs;
    for (final tab in tabs) {
      Future<void> openTab() async {
        await openVerse();
        if (tabs.length < 2 || tabsShown().selected == tab) return;
        await tapIt(
          tester,
          find.descendant(
            of: tabBar,
            matching: find.text(tabsShown().labelOf(tab)),
          ),
          settle: 2,
        );
        expect(tabsShown().selected, tab);
      }

      await openTab();
      await shot('crawl-reader-verse-${tab.name}');
      await crawlScreen(
        tester,
        'Reader verse: ${tab.name}',
        // Bookmark is a switch: tapped once, below.
        skip: {'Bookmark'},
        restore: openTab,
        maxTaps: 15,
        within: verseSheet,
      );
    }

    // A bookmarked verse opens its text from Bookmarks.
    await openVerse();
    await tapIt(
      tester,
      find.descendant(of: verseSheet, matching: find.byTooltip('Bookmark')),
      settle: 2,
    );
    router.go(AppRoutes.home);
    await wait(tester, 1);
    unawaited(router.push('/practice/bookmarks'));
    final bookmark = find.byType(BookmarkCard);
    await waitFor(tester, bookmark, timeout: 20, reason: 'the bookmark');
    await shot('crawl-reader-bookmarks');
    await tapIt(tester, bookmark, settle: 2);
    await waitFor(tester, verse, timeout: 40, reason: 'the bookmarked text');
    // It keeps the translation's edition when one was on screen.
    expect(topLocation(), startsWith('/reader/'));

    expect(crawlErrors(), isEmpty, reason: 'taps that threw or overflowed');
  }, timeout: const Timeout(Duration(minutes: 20)));
}
