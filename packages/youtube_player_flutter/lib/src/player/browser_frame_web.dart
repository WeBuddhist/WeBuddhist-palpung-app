import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Makes [frame], an `<iframe>`, show [address].
void setUpFrame(
  Object frame, {
  required String address,
  required bool takesTaps,
  required void Function() onLoaded,
}) {
  final element = frame as JSObject;
  final style = element['style']! as JSObject;
  style['border'] = 'none'.toJS;
  style['width'] = '100%'.toJS;
  style['height'] = '100%'.toJS;
  if (!takesTaps) style['pointerEvents'] = 'none'.toJS;
  element['allow'] =
      'autoplay; encrypted-media; picture-in-picture; fullscreen'.toJS;
  element['allowFullscreen'] = true.toJS;
  // YouTube refuses to play for a page that does not say where it is.
  element['referrerPolicy'] = 'strict-origin-when-cross-origin'.toJS;
  element['onload'] = onLoaded.toJS;
  element['src'] = address.toJS;
}

/// Sends the player in [frame] a command, as YouTube's own script does.
void sendToFrame(Object frame, String message) {
  final window = (frame as JSObject)['contentWindow'];
  if (window == null) return; // Already taken off the page.
  (window as JSObject).callMethod(
    'postMessage'.toJS,
    message.toJS,
    'https://www.youtube-nocookie.com'.toJS,
  );
}
