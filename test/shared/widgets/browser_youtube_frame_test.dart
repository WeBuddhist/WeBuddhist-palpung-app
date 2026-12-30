import 'package:flutter_test/flutter_test.dart';
// ignore: implementation_imports
import 'package:youtube_player_flutter/src/player/browser_youtube_frame.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

void main() {
  test("a post's video has YouTube's own controls and stays in the page", () {
    final q =
        BrowserYoutubeFrame.address(
          'abc',
          const YoutubePlayerFlags(autoPlay: false),
        ).queryParameters;
    expect(q['playsinline'], '1');
    expect(q['controls'], '1');
    expect(q.containsKey('autoplay'), isFalse);
  });

  test('a silent looping video plays by itself without controls', () {
    final q =
        BrowserYoutubeFrame.address(
          'abc',
          const YoutubePlayerFlags(mute: true, loop: true, hideControls: true),
        ).queryParameters;
    expect(q, containsPair('autoplay', '1'));
    expect(q, containsPair('mute', '1'));
    expect(q, containsPair('controls', '0'));
    // YouTube loops a single video only as a playlist of itself.
    expect(q, containsPair('playlist', 'abc'));
  });

  test("the app's buttons reach the frame", () {
    final sent = <String>[];
    final controller = YoutubePlayerController(initialVideoId: 'abc')
      ..browserCommand = sent.add;
    addTearDown(controller.dispose);
    controller
      ..play()
      ..pause()
      ..seekTo(const Duration(seconds: 7));
    expect(sent.first, '{"event":"command","func":"playVideo","args":[]}');
    expect(sent[1], contains('"pauseVideo"'));
    expect(sent[2], matches(r'"func":"seekTo","args":\[7(\.0)?,true\]'));
  });
}
