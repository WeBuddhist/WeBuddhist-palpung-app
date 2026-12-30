import 'package:flutter/material.dart';

import '../enums/player_state.dart';
import '../utils/youtube_player_controller.dart';
import '../utils/youtube_player_flags.dart';
import 'browser_frame_stub.dart'
    if (dart.library.js_interop) 'browser_frame_web.dart';

/// The player in a browser: YouTube's own page in a frame.
///
/// The web view the phones use cannot send its messages in a browser, so the
/// player waited for "ready" for good. Here YouTube's own controls show, unless
/// [YoutubePlayerFlags.hideControls]: then the frame lets taps through to what
/// the app draws around it. iPhone starts sound only on a tap on the video
/// itself, so the app's own play button could not.
class BrowserYoutubeFrame extends StatefulWidget {
  /// Creates a [BrowserYoutubeFrame].
  const BrowserYoutubeFrame({super.key, required this.controller});

  /// Its flags set the player up; its commands reach the frame.
  final YoutubePlayerController controller;

  /// The page shown for a video.
  static Uri address(String videoId, YoutubePlayerFlags flags) => Uri.https(
        'www.youtube-nocookie.com',
        '/embed/$videoId',
        {
          'playsinline': '1',
          'enablejsapi': '1',
          'rel': '0',
          'controls': flags.hideControls ? '0' : '1',
          if (flags.autoPlay) 'autoplay': '1',
          if (flags.mute) 'mute': '1',
          if (flags.loop) ...{'loop': '1', 'playlist': videoId},
          if (flags.startAt > 0) 'start': '${flags.startAt}',
          if (flags.endAt != null) 'end': '${flags.endAt}',
        },
      );

  @override
  State<BrowserYoutubeFrame> createState() => _BrowserYoutubeFrameState();
}

class _BrowserYoutubeFrameState extends State<BrowserYoutubeFrame> {
  void _created(Object frame) {
    final controller = widget.controller;
    setUpFrame(
      frame,
      address: '${BrowserYoutubeFrame.address(
        controller.initialVideoId,
        controller.flags,
      )}',
      takesTaps: !controller.flags.hideControls,
      onLoaded: () {
        if (!mounted) return;
        controller.browserCommand = (command) => sendToFrame(frame, command);
        // YouTube does not say more without its script. What plays by itself
        // counts as playing, so that covers over the video go away.
        final plays = controller.flags.autoPlay && controller.flags.mute;
        controller.updateValue(
          controller.value.copyWith(
            isReady: true,
            isPlaying: plays,
            playerState: plays ? PlayerState.playing : PlayerState.cued,
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    widget.controller.browserCommand = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView.fromTagName(
        tagName: 'iframe',
        onElementCreated: _created,
      );
}
