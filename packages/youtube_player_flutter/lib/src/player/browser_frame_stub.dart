/// Browsers only; see `browser_frame_web.dart`.
void setUpFrame(
  Object frame, {
  required String address,
  required bool takesTaps,
  required void Function() onLoaded,
}) =>
    throw UnsupportedError('Browsers only');

/// Browsers only; see `browser_frame_web.dart`.
void sendToFrame(Object frame, String message) =>
    throw UnsupportedError('Browsers only');
