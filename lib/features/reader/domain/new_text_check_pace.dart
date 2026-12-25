/// How often a text that lacks the live verse is checked against the
/// library. A verse the library does not have either (the operator's phone
/// holds an old copy) would otherwise have every phone at the event ask
/// again every minute: each check that finds nothing new waits longer.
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
    _nothingNew++;
    return true;
  }

  /// The last check brought a newer version.
  void foundNew() => _nothingNew = 0;
}
