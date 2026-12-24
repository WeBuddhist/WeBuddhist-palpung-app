import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_pecha/features/reader/presentation/style/reader_chinese_scripts.dart';
import 'package:flutter_pecha/features/reader/presentation/utils/reader_toc_titles.dart';

/// A section of the page's table of contents: the innermost titled heading
/// over a run of verses, or a text's title when it has none.
class ReaderPageSection {
  final int source;
  final String id;
  final String title;
  final String language;

  /// The entry to bring to the top: the heading, or the first verse when
  /// the heading was drawn for an earlier source. -1 while the verse it
  /// opens at is not on the page.
  final int entryIndex;

  /// The verse it opens at, to load it when it is not on the page; null for
  /// a section known only from the loaded pages.
  final String? segmentId;

  /// The original's title, when both languages show and [title] is the
  /// translation's.
  final ReaderTitle? original;

  const ReaderPageSection({
    required this.source,
    required this.id,
    required this.title,
    required this.language,
    required this.entryIndex,
    this.segmentId,
    this.original,
  });

  bool get isOnPage => entryIndex >= 0;

  String get key => '$source:$id';

  @override
  bool operator ==(Object other) =>
      other is ReaderPageSection &&
      other.source == source &&
      other.id == id &&
      other.title == title &&
      other.language == language &&
      other.entryIndex == entryIndex &&
      other.segmentId == segmentId &&
      other.original == original;

  @override
  int get hashCode =>
      Object.hash(source, id, title, language, entryIndex, segmentId, original);
}

/// A text of the page as the navigator lists it, with its sections nested.
class ReaderPageText {
  final int source;
  final String title;
  final String language;
  final int entryIndex;

  /// The section the text is named after, left out of [sections].
  final String titleSectionId;

  /// The verse the text opens at while it is not on the page (the page was
  /// loaded from further in), to load it; null when [entryIndex] is it.
  final String? startSegmentId;

  /// The text's start is not on the page and no verse is known to load it
  /// by (no heading opens the text): its first page is loaded instead.
  final bool startsBeforePage;

  /// As [ReaderPageSection.original].
  final ReaderTitle? original;
  final List<ReaderPageSection> sections = [];

  ReaderPageText({
    required this.source,
    required this.title,
    required this.language,
    required this.entryIndex,
    required this.titleSectionId,
    this.startSegmentId,
    this.startsBeforePage = false,
    this.original,
  });

  /// The text as a place to go to: its start.
  ReaderPageSection get start => ReaderPageSection(
    source: source,
    id: titleSectionId,
    title: title,
    language: language,
    entryIndex: startSegmentId == null && !startsBeforePage ? entryIndex : -1,
    segmentId: startSegmentId,
    original: original,
  );

  @override
  bool operator ==(Object other) =>
      other is ReaderPageText &&
      other.source == source &&
      other.title == title &&
      other.language == language &&
      other.entryIndex == entryIndex &&
      other.startSegmentId == startSegmentId &&
      other.startsBeforePage == startsBeforePage &&
      other.original == original &&
      listEquals(other.sections, sections);

  @override
  int get hashCode => Object.hash(
    source,
    title,
    language,
    entryIndex,
    startSegmentId,
    startsBeforePage,
    original,
    Object.hashAll(sections),
  );
}

/// A row of the sections sheet: a section the pill counts, the language its
/// number is written in, the group heading over it, if any ("AFTER THE
/// PUJA"), and on a page of several texts the title of the text it is in,
/// when no row of its own names that text. [isText] marks a row that is a
/// text itself on such a page. [collection] is the chant collection the text
/// is in, when the page holds several.
class ReaderSheetSection {
  final ReaderPageSection section;
  final String numeralLanguage;
  final String? group;
  final String? groupLanguage;
  final String? text;
  final String? textLanguage;
  final bool isText;
  final String? collection;

  /// Whether the text the row belongs to is Simplified Chinese.
  final ReaderChineseScripts chinese;

  /// The original's titles of [group] and [text], as
  /// [ReaderPageSection.original].
  final ReaderTitle? groupOriginal;
  final ReaderTitle? textOriginal;

  const ReaderSheetSection({
    required this.section,
    required this.numeralLanguage,
    this.group,
    this.groupLanguage,
    this.text,
    this.textLanguage,
    this.isText = false,
    this.collection,
    this.chinese = ReaderChineseScripts.none,
    this.groupOriginal,
    this.textOriginal,
  });

  @override
  bool operator ==(Object other) =>
      other is ReaderSheetSection &&
      other.chinese == chinese &&
      other.groupOriginal == groupOriginal &&
      other.textOriginal == textOriginal &&
      other.section == section &&
      other.numeralLanguage == numeralLanguage &&
      other.group == group &&
      other.groupLanguage == groupLanguage &&
      other.text == text &&
      other.textLanguage == textLanguage &&
      other.isText == isText &&
      other.collection == collection;

  @override
  int get hashCode => Object.hash(
    section,
    numeralLanguage,
    group,
    groupLanguage,
    text,
    textLanguage,
    isText,
    collection,
    chinese,
    groupOriginal,
    textOriginal,
  );
}

/// What the sections sheet shows: the sections the pill counts, in order.
class ReaderSectionsSnapshot {
  final List<ReaderSheetSection> sections;

  /// Texts of the page not loaded yet; they count towards the total.
  final int pendingSources;

  /// More than one text on the page: the sheet rules them apart.
  final bool severalTexts;

  /// The section holding the verse the puja leader is on, while the reader
  /// follows a live recitation.
  final String? liveKey;

  const ReaderSectionsSnapshot({
    required this.sections,
    required this.pendingSources,
    this.severalTexts = false,
    this.liveKey,
  });

  const ReaderSectionsSnapshot.empty()
    : sections = const [],
      pendingSources = 0,
      severalTexts = false,
      liveKey = null;

  @override
  bool operator ==(Object other) =>
      other is ReaderSectionsSnapshot &&
      other.pendingSources == pendingSources &&
      other.severalTexts == severalTexts &&
      other.liveKey == liveKey &&
      listEquals(other.sections, sections);

  @override
  int get hashCode =>
      Object.hash(
        pendingSources,
        severalTexts,
        liveKey,
        Object.hashAll(sections),
      );
}
