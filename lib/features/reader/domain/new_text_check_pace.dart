/// What a check of a text against the library came to.
enum NewTextCheck {
  /// A newer version is on the page.
  newer,

  /// The library has the same verses.
  same,

  /// The library did not answer, or was not asked.
  noAnswer,
}

/// How often a text that lacks the live verse is checked against the
/// library. A verse the library does not have either (the operator's phone
/// holds an old copy) would otherwise have every phone at the event ask
/// again every minute: each check that finds nothing new waits longer. One
/// that got no answer does not, so a phone on weak Wi-Fi catches up soon
/// after it is back.
class NewTextCheckPace {
  static const List<Duration> waits = [
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];

  DateTime? _last;
  int _nothingNew = 0;

  /// Whether a check is due at [now]; one that is counts as made.
  bool take(DateTime now) {
    final last = _last;
    if (last != null &&
        now.difference(last) < waits[_nothingNew.clamp(1, waits.length) - 1]) {
      return false;
    }
    _last = now;
    return true;
  }

  /// The check made last came to [result].
  void heard(NewTextCheck result) {
    switch (result) {
      case NewTextCheck.newer:
        _nothingNew = 0;
      case NewTextCheck.same:
        _nothingNew++;
      case NewTextCheck.noAnswer:
        break;
    }
  }
}
