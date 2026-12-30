import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_pecha/core/platform/device_files.dart';
import 'package:flutter_pecha/core/platform/web_files.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2]);
  final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2]);

  test('a photo without an ending gets the one its content calls for', () {
    expect(nameWithExtension('0a1b-2c', jpeg), '0a1b-2c.jpg');
    expect(nameWithExtension('0a1b-2c', png), '0a1b-2c.png');
    expect(nameWithExtension('verse.png', jpeg), 'verse.png');
    expect(nameWithExtension('note', Uint8List.fromList([1, 2])), 'note');
    expect(imageKind(Uint8List(0)), isNull);
  });

  test('in a browser a temporary file is written, read and deleted', () async {
    await IOOverrides.runWithIOOverrides(() async {
      final file = File('/tmp/card.png');
      expect(await file.exists(), isFalse);
      await expectLater(
        file.readAsBytes(),
        throwsA(isA<FileSystemException>()),
      );

      await file.writeAsBytes(png);
      // Another `File` for the same path, as the share code makes.
      final again = File('/tmp/card.png');
      expect(await again.readAsBytes(), png);
      expect(await again.length(), png.length);
      expect(await again.openRead(1, 3).single, [0x50, 0x4E]);

      await again.delete();
      expect(file.existsSync(), isFalse);
    }, WebFiles());
  });

  test('in a browser other file calls say so', () {
    IOOverrides.runWithIOOverrides(() {
      expect(() => File('/tmp/a').statSync(), throwsUnsupportedError);
    }, WebFiles());
  });
}
