import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Goes up by one each time the saved copy of a text (by edition id, and by
/// its text id) gives way to a newer version. What was read from the old copy
/// watches it, so nothing keeps showing verses the library no longer has.
final savedTextRevisionProvider = StateProvider.family<int, String>(
  (ref, id) => 0,
);
